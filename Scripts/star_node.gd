extends Node2D

# --- КОНСТАНТЫ И РЕСУРСЫ ---
const TEX_MAIN = preload("res://Textures/Space_bodies/star_mainbody.png")
const TEX_GLOW = preload("res://Textures/Space_bodies/star_glow.png")
const TEX_CORONA = preload("res://Textures/Space_bodies/star_glow_corona.png")
const TEX_BACKUP = preload("res://Textures/bg_star.png")
const SHADER_CORONA = preload("res://resources/star_shader.gdshader")

# --- БАЗОВЫЕ ПАРАМЕТРЫ ---
var star_type: String = "yellow"
var size: float = 1000.0  # Диаметр из Global
var mass: float = 1.0     # Масса звезды в единицах Солнца

# --- ОРБИТАЛЬНЫЕ ПАРАМЕТРЫ ---
var orbital_radius: float = 0.0
var orbital_period: float = 0.0
var initial_angle: float = 0.0
var orbital_angle: float = 0.0
var parent_star: Node2D = null  # ссылка на центр орбиты

# --- ВНУТРЕННИЕ ПЕРЕМЕННЫЕ ---
var base_scale: Vector2
var bodies_in_grav: Array = []

# --- УЗЛЫ (NODES) ---
@onready var sprite: Sprite2D = $Sprite2D
@onready var glow_light: PointLight2D = sprite.get_node("GlowLight")
@onready var player = Global.get_player()

var backup: Sprite2D
var corona: Sprite2D
var core_glow: Sprite2D
var log_timer: Timer

# ==============================================================================
# INITIALIZATION
# ==============================================================================

func _ready() -> void:
	_setup_transform()
	_setup_visuals()
	_setup_gravity_well()
	_setup_logging()
	
	add_to_group("celestial_bodies")

func _setup_transform() -> void:
	sprite.texture = TEX_MAIN
	base_scale = Vector2(size / sprite.texture.get_width(), size / sprite.texture.get_height())
	sprite.scale = base_scale
	self.scale = Vector2(1, 1)
	
	orbital_angle = initial_angle
	if parent_star:
		global_position = parent_star.global_position + Vector2(cos(orbital_angle), sin(orbital_angle)) * orbital_radius
	else:
		global_position = Vector2.ZERO

func _setup_visuals() -> void:
	var base_color = get_star_color(size)
	sprite.modulate = base_color
	print("StarNode: size = ", size, " → modulate = ", sprite.modulate)

	# --- Setup Glow Light ---
	glow_light.texture = TEX_GLOW
	glow_light.energy = 2 + (size / 250_000.0) * 0.5
	glow_light.shadow_enabled = true
	glow_light.color = make_warmer_color(base_color, 0.25)
	glow_light.shadow_filter = PointLight2D.SHADOW_FILTER_PCF5
	glow_light.shadow_filter_smooth = 2.0
	glow_light.scale = Vector2(1.5, 1.5)
	glow_light.texture_scale = 1.5
	glow_light.range_layer_min = -200
	glow_light.range_layer_max = 200
	
	# --- Setup Corona ---
	corona = Sprite2D.new()
	corona.name = "Corona"
	corona.texture = TEX_CORONA
	corona.scale = Vector2(2.5, 2.5) 
	
	var corona_mat = ShaderMaterial.new()
	corona_mat.shader = SHADER_CORONA
	corona_mat.set_shader_parameter("color_core", make_cooler_color(base_color, 0.4))
	corona_mat.set_shader_parameter("color_mid", base_color)
	corona_mat.set_shader_parameter("color_tip", make_warmer_color(base_color, 0.5))
	corona_mat.set_shader_parameter("inner_radius", 0.20) 
	corona_mat.set_shader_parameter("max_width", 0.3)
	
	corona.material = corona_mat
	sprite.add_child(corona)

	# --- Setup Backup ---
	backup = Sprite2D.new()
	backup.name = "Backup_star"
	backup.texture = TEX_BACKUP
	backup.modulate = base_color
	add_child(backup)
	
	# --- Setup Core Glow ---
	core_glow = Sprite2D.new()
	core_glow.name = "CoreGlow"
	core_glow.texture = TEX_GLOW
	core_glow.scale = Vector2(0.6, 0.6)
	core_glow.modulate = make_cooler_color(base_color, 0.5)
	
	var core_mat = CanvasItemMaterial.new()
	core_mat.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
	core_glow.material = core_mat
	
	sprite.add_child(core_glow)

func _setup_gravity_well() -> void:
	var gravity_well = Area2D.new()
	var gravity_well_collision = CollisionShape2D.new()
	gravity_well_collision.shape = CircleShape2D.new()
	gravity_well_collision.shape.radius = size / 2.0
	
	gravity_well.connect("body_entered", Callable(self, "_on_body_entered_grav"))
	gravity_well.connect("body_exited", Callable(self, "_on_body_exited_grav"))
	
	gravity_well.add_child(gravity_well_collision)
	add_child(gravity_well)

func _setup_logging() -> void:
	log_timer = Timer.new()
	add_child(log_timer)
	log_timer.timeout.connect(log_positions)
	log_timer.wait_time = 10.0
	log_timer.autostart = true
	log_timer.one_shot = false
	log_timer.start()
	
	print("StarNode: _ready called. Timer created and started.")
	print("StarNode: Spawn size: ", size, ", Texture size: ", sprite.texture.get_size(), ", Base scale: ", base_scale)
	
	if Engine.get_frames_drawn() % 600 == 0:
		log_positions()

# ==============================================================================
# PHYSICS & UPDATE LOGIC
# ==============================================================================

func _physics_process(delta: float) -> void:
	_update_orbit(delta)
	_update_z_indices()
	_update_visuals()
	_apply_gravity()

func _update_orbit(delta: float) -> void:
	if parent_star:
		orbital_angle += (2 * PI / orbital_period) * delta
		global_position = parent_star.global_position + Vector2(cos(orbital_angle), sin(orbital_angle)) * orbital_radius

func _update_z_indices() -> void:
	if core_glow and glow_light and corona and backup:
		core_glow.z_index = z_index + 1
		glow_light.z_index = z_index - 2
		corona.z_index = z_index - 1
		backup.z_index = z_index - 10

func _update_visuals() -> void:
	if not player:
		player = Global.get_player()
		return

	var viewport = get_viewport()
	var camera = viewport.get_camera_2d()
	var camera_center = camera.global_position if camera else player.global_position
	var distance = global_position.distance_to(camera_center)
	
	var zoom_factor = camera.zoom if camera else Vector2(1, 1)
	var viewport_size = viewport.get_visible_rect().size
	var effective_size = viewport_size / zoom_factor
	var half_size = effective_size / 2.0
	
	sprite.visible = true
	var max_dist = Global.region_size / 4.0
	
	if distance > 0:
		var direction = (global_position - camera_center).normalized()
		var screen_radius = (half_size.x + half_size.y) / 2.0
		var screen_dist = screen_radius
		
		var k = 2.0 / max_dist
		var g = 1 - 1.0 / (1 + k * distance)
		var g_max = 1 - 1.0 / (1 + k * max_dist)
		var dist_norm = g / g_max if g_max > 0 else 0
		
		var scale_factor: float
		if distance < size / 4.0:
			scale_factor = 0.5
		else:
			scale_factor = 0.5 / (1 + 0.02 * (distance - size / 4.0))
		
		var apparent_distance = dist_norm * screen_dist * 1.2
		var apparent_pos = camera_center + direction * apparent_distance
		
		sprite.position = apparent_pos - global_position
		sprite.scale = base_scale * scale_factor / zoom_factor.x
		
		# Обновление Backup
		backup.position = sprite.position
		backup.rotation = camera.rotation if camera else 0.0
		var fixed_scale = 32.0 / backup.texture.get_width()
		var backup_scale_factor = 1 / (1 + 0.000001 * distance)
		backup.scale = Vector2(fixed_scale, fixed_scale) * backup_scale_factor / zoom_factor.x
		
	else:
		# Сброс позиций при точном совпадении
		sprite.scale = base_scale
		sprite.position = Vector2.ZERO
		
		backup.position = Vector2.ZERO
		var fixed_scale = 32.0 / backup.texture.get_width()
		backup.scale = Vector2(fixed_scale, fixed_scale) / zoom_factor.x

func _apply_gravity() -> void:
	for body in bodies_in_grav:
		var dir_to_center = (global_position - body.global_position).normalized()
		var dist = global_position.distance_to(body.global_position)
		var max_r = size 
		
		if dist <= max_r and dist > 0:
			var accel_mag = 320.0 * mass * (1 - dist / max_r)
			body.apply_central_force(dir_to_center * accel_mag * body.mass)

# ==============================================================================
# COLOR & TEMPERATURE UTILITIES
# ==============================================================================

func get_star_type(s: float) -> String:
	if s < 150_000: return "red"
	elif s < 225_000: return "orange"
	elif s < 300_000: return "yellow"
	elif s < 400_000: return "white"
	else: return "blue"

func get_star_color(star_size: float) -> Color:
	if star_size < 150_000:
		return Color(1.12, 0.12, 0.19, 1.0).lerp(Color(1.0, 0.45, 0.1, 1.0), clamp((star_size - 100_000) / 50_000.0, 0.0, 1.0))
	elif star_size < 225_000:
		return Color(1.0, 0.45, 0.1, 1.0).lerp(Color(1.0, 0.84, 0.20, 1.0), clamp((star_size - 150_000) / 75_000.0, 0.0, 1.0))
	elif star_size < 300_000:
		return Color(1.0, 0.84, 0.20, 1.0).lerp(Color(0.98, 0.98, 1.0), clamp((star_size - 225_000) / 75_000.0, 0.0, 1.0))
	elif star_size < 400_000:
		return Color(0.98, 0.98, 1.0).lerp(Color(0.5, 0.85, 1.0, 1.0), clamp((star_size - 300_000) / 100_000.0, 0.0, 1.0))
	else:
		return Color(0.5, 0.85, 1.0, 1.0).lerp(Color(0.0, 0.74, 0.98, 1.0), clamp((star_size - 400_000) / 100_000.0, 0.0, 1.0))

func make_warmer_color(col: Color, strength: float = 0.15) -> Color:
	return _adjust_temperature(col, strength, false)

func make_cooler_color(col: Color, strength: float = 0.15) -> Color:
	return _adjust_temperature(col, strength, true)

# Объединенная логика для warmer/cooler цветов (убрано дублирование)
func _adjust_temperature(base_color: Color, strength: float, is_cooler: bool) -> Color:
	var factor = 1.0 + strength if is_cooler else 1.0 - strength
	var limit_size = 500_000.0 if is_cooler else 100_000.0
	var effective_size = size * factor
	var out_of_bounds = (effective_size > limit_size) if is_cooler else (effective_size < limit_size)
	
	if out_of_bounds:
		var extreme_color = Color(0.1, 0.5, 1.0, 1.0) if is_cooler else Color(0.8, 0.1, 0.1, 1.0)
		var norm = clamp(abs(effective_size - limit_size) / limit_size, 0.0, 1.0)
		return get_star_color(limit_size).lerp(extreme_color, norm)
		
	var adjusted_col = get_star_color(effective_size)
	var s = clamp(adjusted_col.s * (1.0 - strength * 0.3), 0.4, 1.0)
	
	return Color.from_hsv(adjusted_col.h, s, adjusted_col.v, base_color.a)

# ==============================================================================
# SIGNALS & DEBUG
# ==============================================================================

func _on_body_entered_grav(body: Node2D) -> void:
	if body is RigidBody2D:
		bodies_in_grav.append(body)

func _on_body_exited_grav(body: Node2D) -> void:
	if body is RigidBody2D:
		bodies_in_grav.erase(body)

func log_positions() -> void:
	#if player:
		#var viewport = get_viewport()
		#var camera = viewport.get_camera_2d()
		#var zoom_factor = Vector2(1, 1)
		#if camera:
			#zoom_factor = camera.zoom
		#print("Log: Player pos: ", player.global_position)
		#print("Log: Camera pos: ", camera.global_position if camera else "No camera")
		#print("Log: Camera zoom: ", zoom_factor)
		#print("Log: Star pos: ", global_position)
		#print("Log: Sprite global pos: ", sprite.global_position)
		#print("Log: Sprite scale: ", sprite.scale)
		#
		#var camera_center = camera.global_position if camera else player.global_position
		#var distance = global_position.distance_to(camera_center)
		#print("Log: Distance: ", distance)
		#var direction = (global_position - camera_center).normalized()
		#print("Log: Direction: ", direction)
		#var viewport_size = viewport.get_visible_rect().size
		#var effective_size = viewport_size / zoom_factor
		#var half_size = effective_size / 2
		#var screen_dist = INF
		#if abs(direction.x) > 0.0001:
			#var tx = half_size.x / abs(direction.x)
			#screen_dist = min(screen_dist, tx)
		#if abs(direction.y) > 0.0001:
			#var ty = half_size.y / abs(direction.y)
			#screen_dist = min(screen_dist, ty)
		#if screen_dist == INF:
			#screen_dist = min(half_size.x, half_size.y)
		#print("Log: Screen Dist: ", screen_dist)
		#var max_dist = Global.region_size / 2
		#print("Log: Max Dist (half region): ", max_dist)
		#var dist_norm = clamp(distance / max_dist, 0, 1)
		#print("Log: Dist Norm: ", dist_norm)
		#var scale_factor = 1 / (1 + 0.01 * distance)
		#print("Log: Scale Factor: ", scale_factor)
		#var apparent_distance = dist_norm * screen_dist
		#var apparent_pos = camera_center + direction * apparent_distance
		#print("Log: Apparent Pos: ", apparent_pos)
		#print("Log: Apparent Distance: ", apparent_distance)
		#print("Log: Expected Sprite Local Pos: ", apparent_pos - global_position)
		#print("Log: Effective Sprite Size: ", sprite.scale * sprite.texture.get_size())
	#else:
		#print("StarNode: log_positions: Player is null.")
	pass
